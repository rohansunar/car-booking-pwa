export type RidePointType = 'pickup' | 'dropoff' | 'both'
export type RidePointUse = 'pickup' | 'dropoff'

export type RidePoint = {
  id: string
  name: string
  point_type: RidePointType
  address: string
  landmark?: string
}

const ridePoints: Record<string, RidePoint[]> = {
  Siliguri: [
    {
      id: '61000000-0000-4000-8000-000000000001',
      name: 'Tenzing Norgay Bus Terminus',
      point_type: 'pickup',
      address: 'Hill Cart Road, Siliguri',
      landmark: 'Main bus terminal',
    },
    {
      id: '61000000-0000-4000-8000-000000000002',
      name: 'NJP Railway Station',
      point_type: 'both',
      address: 'New Jalpaiguri, Siliguri',
      landmark: 'Station entrance',
    },
    {
      id: '61000000-0000-4000-8000-000000000003',
      name: 'Bagdogra Airport',
      point_type: 'both',
      address: 'Bagdogra, Siliguri',
      landmark: 'Airport arrivals',
    },
  ],
  Darjeeling: [
    {
      id: '61000000-0000-4000-8000-000000000004',
      name: 'Chowk Bazaar',
      point_type: 'both',
      address: 'Chowk Bazaar, Darjeeling',
    },
    {
      id: '61000000-0000-4000-8000-000000000005',
      name: 'Darjeeling Mall',
      point_type: 'both',
      address: 'Chowrasta, Darjeeling',
    },
    {
      id: '61000000-0000-4000-8000-000000000006',
      name: 'Darjeeling Railway Station',
      point_type: 'dropoff',
      address: 'Darjeeling, West Bengal',
    },
  ],
  Kurseong: [
    {
      id: '61000000-0000-4000-8000-000000000007',
      name: 'Kurseong Motor Stand',
      point_type: 'both',
      address: 'Hill Cart Road, Kurseong',
    },
    {
      id: '61000000-0000-4000-8000-000000000008',
      name: 'Kurseong Railway Station',
      point_type: 'both',
      address: 'Kurseong, West Bengal',
    },
    {
      id: '61000000-0000-4000-8000-000000000009',
      name: "Eagle's Crag",
      point_type: 'both',
      address: 'Kurseong, West Bengal',
    },
  ],
  Gangtok: [
    {
      id: '61000000-0000-4000-8000-000000000010',
      name: 'Deorali Taxi Stand',
      point_type: 'both',
      address: 'Deorali, Gangtok',
    },
    {
      id: '61000000-0000-4000-8000-000000000011',
      name: 'MG Marg',
      point_type: 'both',
      address: 'Gangtok, Sikkim',
    },
    {
      id: '61000000-0000-4000-8000-000000000012',
      name: 'Vajra Taxi Stand',
      point_type: 'both',
      address: 'Gangtok, Sikkim',
    },
  ],
  Kalimpong: [
    {
      id: '61000000-0000-4000-8000-000000000013',
      name: 'Kalimpong Bus Stand',
      point_type: 'both',
      address: 'Kalimpong, West Bengal',
    },
    {
      id: '61000000-0000-4000-8000-000000000014',
      name: 'Damber Chowk',
      point_type: 'both',
      address: 'Kalimpong, West Bengal',
    },
    {
      id: '61000000-0000-4000-8000-000000000015',
      name: '10th Mile',
      point_type: 'both',
      address: 'Kalimpong, West Bengal',
    },
  ],
  Sonada: [
    {
      id: '61000000-0000-4000-8000-000000000016',
      name: 'Sonada Bazaar',
      point_type: 'both',
      address: 'Sonada, West Bengal',
    },
    {
      id: '61000000-0000-4000-8000-000000000017',
      name: 'Sonada Railway Station',
      point_type: 'both',
      address: 'Sonada, West Bengal',
    },
    {
      id: '61000000-0000-4000-8000-000000000018',
      name: 'Sonada Taxi Stand',
      point_type: 'both',
      address: 'Sonada, West Bengal',
    },
  ],
}

export function getRidePoints(city: string, use: RidePointUse): RidePoint[] {
  return (ridePoints[city] ?? []).filter((point) => point.point_type === use || point.point_type === 'both')
}

export function getRidePointById(city: string, pointId: string, use: RidePointUse): RidePoint | undefined {
  return getRidePoints(city, use).find((point) => point.id === pointId)
}
