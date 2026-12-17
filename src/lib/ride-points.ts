export type RidePointType = 'pickup' | 'dropoff' | 'both'
export type RidePointUse = 'pickup' | 'dropoff'

export type RidePoint = {
  id: string
  name: string
  point_type: RidePointType
}

const ridePoints: Record<string, RidePoint[]> = {
  Siliguri: [
    {
      id: '61000000-0000-4000-8000-000000000001',
      name: 'Tenzing Norgay Bus Terminus',
      point_type: 'pickup',
    },
    {
      id: '61000000-0000-4000-8000-000000000002',
      name: 'NJP Railway Station',
      point_type: 'both',
    },
    {
      id: '61000000-0000-4000-8000-000000000003',
      name: 'Bagdogra Airport',
      point_type: 'both',
    },
  ],
  Darjeeling: [
    {
      id: '61000000-0000-4000-8000-000000000004',
      name: 'Chowk Bazaar',
      point_type: 'both',
    },
    {
      id: '61000000-0000-4000-8000-000000000005',
      name: 'Darjeeling Mall',
      point_type: 'both',
    },
    {
      id: '61000000-0000-4000-8000-000000000006',
      name: 'Darjeeling Railway Station',
      point_type: 'dropoff',
    },
  ],
  Kurseong: [
    {
      id: '61000000-0000-4000-8000-000000000007',
      name: 'Kurseong Motor Stand',
      point_type: 'both',
    },
    {
      id: '61000000-0000-4000-8000-000000000008',
      name: 'Kurseong Railway Station',
      point_type: 'both',
    },
    {
      id: '61000000-0000-4000-8000-000000000009',
      name: "Eagle's Crag",
      point_type: 'both',
    },
  ],
  Gangtok: [
    {
      id: '61000000-0000-4000-8000-000000000010',
      name: 'Deorali Taxi Stand',
      point_type: 'both',
    },
    {
      id: '61000000-0000-4000-8000-000000000011',
      name: 'MG Marg',
      point_type: 'both',
    },
    {
      id: '61000000-0000-4000-8000-000000000012',
      name: 'Vajra Taxi Stand',
      point_type: 'both',
    },
  ],
  Kalimpong: [
    {
      id: '61000000-0000-4000-8000-000000000013',
      name: 'Kalimpong Bus Stand',
      point_type: 'both',
    },
    {
      id: '61000000-0000-4000-8000-000000000014',
      name: 'Damber Chowk',
      point_type: 'both',
    },
    {
      id: '61000000-0000-4000-8000-000000000015',
      name: '10th Mile',
      point_type: 'both',
    },
  ],
  Sonada: [
    {
      id: '61000000-0000-4000-8000-000000000016',
      name: 'Sonada Bazaar',
      point_type: 'both',
    },
    {
      id: '61000000-0000-4000-8000-000000000017',
      name: 'Sonada Railway Station',
      point_type: 'both',
    },
    {
      id: '61000000-0000-4000-8000-000000000018',
      name: 'Sonada Taxi Stand',
      point_type: 'both',
    },
  ],
}

export function getRidePoints(city: string, use: RidePointUse): RidePoint[] {
  return (ridePoints[city] ?? []).filter((point) => point.point_type === use || point.point_type === 'both')
}

export function getRidePointById(city: string, pointId: string, use: RidePointUse): RidePoint | undefined {
  return getRidePoints(city, use).find((point) => point.id === pointId)
}
